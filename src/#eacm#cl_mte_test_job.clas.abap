CLASS /eacm/cl_mte_test_job DEFINITION
  PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_apj_dt_exec_object.
    INTERFACES if_apj_rt_exec_object.
ENDCLASS.



CLASS /EACM/CL_MTE_TEST_JOB IMPLEMENTATION.


  METHOD if_apj_dt_exec_object~get_parameters.
    CLEAR et_parameter_def.
    CLEAR et_parameter_val.
  ENDMETHOD.


  METHOD if_apj_rt_exec_object~execute.
    /eacm/cl_mte_test_request=>run_pending( ).
  ENDMETHOD.
ENDCLASS.
